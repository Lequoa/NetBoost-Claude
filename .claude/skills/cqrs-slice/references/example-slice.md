# Example slice

Use this only when the solution has no slice to copy from. Each heading is the file's path.

## Shared files (create once)

### `src/YourApp.Domain/Common/Result.cs`

```csharp
using System.Diagnostics.CodeAnalysis;

namespace YourApp.Domain.Common;

public enum ErrorType
{
    Validation,
    NotFound,
    Conflict
}

public sealed record Error(string Code, string Message, ErrorType Type);

public class Result
{
    protected Result(Error? error) => Error = error;

    public Error? Error { get; }

    [MemberNotNullWhen(false, nameof(Error))]
    public bool IsSuccess => Error is null;

    public static Result Success() => new(null);

    public static implicit operator Result(Error error) => new(error);
}

public sealed class Result<T> : Result
    where T : notnull
{
    private readonly T? _value;

    private Result(T? value, Error? error) : base(error) => _value = value;

    public T Value => IsSuccess && _value is not null
        ? _value
        : throw new InvalidOperationException("A failed result has no value.");

    public static implicit operator Result<T>(T value) => new(value, null);

    public static implicit operator Result<T>(Error error) => new(default, error);
}
```

### `src/YourApp.Application/Abstractions/Messaging.cs`

```csharp
using YourApp.Domain.Common;

namespace YourApp.Application.Abstractions;

public interface ICommand<TResponse>
    where TResponse : notnull;

public interface ICommandHandler<in TCommand, TResponse>
    where TCommand : ICommand<TResponse>
    where TResponse : notnull
{
    Task<Result<TResponse>> HandleAsync(TCommand command, CancellationToken cancellationToken = default);
}

public interface IQuery<TResponse>
    where TResponse : notnull;

public interface IQueryHandler<in TQuery, TResponse>
    where TQuery : IQuery<TResponse>
    where TResponse : notnull
{
    Task<Result<TResponse>> HandleAsync(TQuery query, CancellationToken cancellationToken = default);
}
```

### `src/YourApp.Application/Abstractions/IUnitOfWork.cs`

```csharp
namespace YourApp.Application.Abstractions;

public interface IUnitOfWork
{
    Task SaveChangesAsync(CancellationToken cancellationToken = default);
}
```

### `src/YourApp.Application/Abstractions/ValidatingCommandHandler.cs`

```csharp
using FluentValidation;
using YourApp.Domain.Common;

namespace YourApp.Application.Abstractions;

internal sealed class ValidatingCommandHandler<TCommand, TResponse>(
    ICommandHandler<TCommand, TResponse> inner,
    IEnumerable<IValidator<TCommand>> validators) : ICommandHandler<TCommand, TResponse>
    where TCommand : ICommand<TResponse>
    where TResponse : notnull
{
    public async Task<Result<TResponse>> HandleAsync(TCommand command, CancellationToken cancellationToken = default)
    {
        foreach (var validator in validators)
        {
            var validation = await validator.ValidateAsync(command, cancellationToken);
            if (!validation.IsValid)
            {
                return new Error("Validation.Failed", validation.ToString("; "), ErrorType.Validation);
            }
        }

        return await inner.HandleAsync(command, cancellationToken);
    }
}
```

### `src/YourApp.Application/DependencyInjection.cs`

```csharp
using FluentValidation;
using Microsoft.Extensions.DependencyInjection;
using YourApp.Application.Abstractions;
using YourApp.Application.Orders.CreateOrder;
using YourApp.Application.Orders.GetOrder;

namespace YourApp.Application;

public static class DependencyInjection
{
    public static IServiceCollection AddApplication(this IServiceCollection services)
    {
        services.AddValidatorsFromAssembly(typeof(DependencyInjection).Assembly, includeInternalTypes: true);

        services.AddCommandHandler<CreateOrderCommand, Guid, CreateOrderCommandHandler>();
        services.AddScoped<IQueryHandler<GetOrderQuery, OrderDto>, GetOrderQueryHandler>();

        return services;
    }

    private static void AddCommandHandler<TCommand, TResponse, THandler>(this IServiceCollection services)
        where TCommand : ICommand<TResponse>
        where TResponse : notnull
        where THandler : class, ICommandHandler<TCommand, TResponse>
    {
        services.AddScoped<THandler>();
        services.AddScoped<ICommandHandler<TCommand, TResponse>>(provider =>
            new ValidatingCommandHandler<TCommand, TResponse>(
                provider.GetRequiredService<THandler>(),
                provider.GetServices<IValidator<TCommand>>()));
    }
}
```

### `src/YourApp.Api/Endpoints/ErrorExtensions.cs`

```csharp
using Microsoft.AspNetCore.Http.HttpResults;
using YourApp.Domain.Common;

namespace YourApp.Api.Endpoints;

internal static class ErrorExtensions
{
    public static ProblemHttpResult ToProblem(this Error error) => TypedResults.Problem(
        title: error.Code,
        detail: error.Message,
        statusCode: error.Type switch
        {
            ErrorType.Validation => StatusCodes.Status400BadRequest,
            ErrorType.NotFound => StatusCodes.Status404NotFound,
            ErrorType.Conflict => StatusCodes.Status409Conflict,
            _ => StatusCodes.Status500InternalServerError
        });
}
```

In `Program.cs`, call `builder.Services.AddApplication()` and map each feature, such as `app.MapOrderEndpoints()`. Also register the `Infrastructure` implementations, including `IUnitOfWork`.

## Example slice: `CreateOrder` and `GetOrder`

### `src/YourApp.Domain/Orders/Order.cs`

```csharp
using YourApp.Domain.Common;

namespace YourApp.Domain.Orders;

public sealed class Order
{
    public const int MaxQuantity = 100;

    private Order(Guid id, string sku, int quantity)
    {
        Id = id;
        Sku = sku;
        Quantity = quantity;
    }

    public Guid Id { get; private set; }

    public string Sku { get; private set; }

    public int Quantity { get; private set; }

    // Business invariant: enforced here however the order is created.
    public static Result<Order> Create(string sku, int quantity) =>
        quantity is < 1 or > MaxQuantity
            ? OrderErrors.InvalidQuantity
            : new Order(Guid.CreateVersion7(), sku, quantity);
}
```

### `src/YourApp.Domain/Orders/OrderErrors.cs`

```csharp
using YourApp.Domain.Common;

namespace YourApp.Domain.Orders;

public static class OrderErrors
{
    public static readonly Error InvalidQuantity =
        new("Order.InvalidQuantity", $"Quantity must be between 1 and {Order.MaxQuantity}.", ErrorType.Validation);

    public static Error NotFound(Guid id) =>
        new("Order.NotFound", $"Order {id} was not found.", ErrorType.NotFound);
}
```

### `src/YourApp.Domain/Orders/IOrderRepository.cs`

```csharp
namespace YourApp.Domain.Orders;

public interface IOrderRepository
{
    Task AddAsync(Order order, CancellationToken cancellationToken = default);
}
```

### `src/YourApp.Application/Orders/CreateOrder/CreateOrderCommand.cs`

```csharp
using YourApp.Application.Abstractions;

namespace YourApp.Application.Orders.CreateOrder;

public sealed record CreateOrderCommand(string Sku, int Quantity) : ICommand<Guid>;
```

### `src/YourApp.Application/Orders/CreateOrder/CreateOrderCommandValidator.cs`

```csharp
using FluentValidation;

namespace YourApp.Application.Orders.CreateOrder;

internal sealed class CreateOrderCommandValidator : AbstractValidator<CreateOrderCommand>
{
    public CreateOrderCommandValidator() => RuleFor(command => command.Sku).NotEmpty().MaximumLength(50);
}
```

### `src/YourApp.Application/Orders/CreateOrder/CreateOrderCommandHandler.cs`

```csharp
using YourApp.Application.Abstractions;
using YourApp.Domain.Common;
using YourApp.Domain.Orders;

namespace YourApp.Application.Orders.CreateOrder;

internal sealed class CreateOrderCommandHandler(IOrderRepository orders, IUnitOfWork unitOfWork)
    : ICommandHandler<CreateOrderCommand, Guid>
{
    public async Task<Result<Guid>> HandleAsync(
        CreateOrderCommand command,
        CancellationToken cancellationToken = default)
    {
        var result = Order.Create(command.Sku, command.Quantity);
        if (!result.IsSuccess)
        {
            return result.Error;
        }

        await orders.AddAsync(result.Value, cancellationToken);
        await unitOfWork.SaveChangesAsync(cancellationToken);

        return result.Value.Id;
    }
}
```

### `src/YourApp.Application/Orders/IOrderReader.cs`

```csharp
using YourApp.Application.Orders.GetOrder;

namespace YourApp.Application.Orders;

// Implemented in Infrastructure with AsNoTracking() and Select(...) to the DTO.
public interface IOrderReader
{
    Task<OrderDto?> GetByIdAsync(Guid id, CancellationToken cancellationToken = default);
}
```

### `src/YourApp.Application/Orders/GetOrder/GetOrderQuery.cs`

```csharp
using YourApp.Application.Abstractions;

namespace YourApp.Application.Orders.GetOrder;

public sealed record GetOrderQuery(Guid Id) : IQuery<OrderDto>;

public sealed record OrderDto(Guid Id, string Sku, int Quantity);
```

### `src/YourApp.Application/Orders/GetOrder/GetOrderQueryHandler.cs`

```csharp
using YourApp.Application.Abstractions;
using YourApp.Domain.Common;
using YourApp.Domain.Orders;

namespace YourApp.Application.Orders.GetOrder;

internal sealed class GetOrderQueryHandler(IOrderReader orders) : IQueryHandler<GetOrderQuery, OrderDto>
{
    public async Task<Result<OrderDto>> HandleAsync(GetOrderQuery query, CancellationToken cancellationToken = default)
    {
        var order = await orders.GetByIdAsync(query.Id, cancellationToken);
        return order is null ? OrderErrors.NotFound(query.Id) : order;
    }
}
```

### `src/YourApp.Api/Endpoints/OrderEndpoints.cs`

```csharp
using Microsoft.AspNetCore.Http.HttpResults;
using YourApp.Application.Abstractions;
using YourApp.Application.Orders.CreateOrder;
using YourApp.Application.Orders.GetOrder;

namespace YourApp.Api.Endpoints;

internal static class OrderEndpoints
{
    public static IEndpointRouteBuilder MapOrderEndpoints(this IEndpointRouteBuilder app)
    {
        var group = app.MapGroup("/orders").WithTags("Orders");
        group.MapPost("/", CreateAsync);
        group.MapGet("/{id:guid}", GetAsync);
        return app;
    }

    private static async Task<Results<Created<Guid>, ProblemHttpResult>> CreateAsync(
        CreateOrderCommand command,
        ICommandHandler<CreateOrderCommand, Guid> handler,
        CancellationToken cancellationToken = default)
    {
        var result = await handler.HandleAsync(command, cancellationToken);
        return result.IsSuccess
            ? TypedResults.Created($"/orders/{result.Value}", result.Value)
            : result.Error.ToProblem();
    }

    private static async Task<Results<Ok<OrderDto>, ProblemHttpResult>> GetAsync(
        Guid id,
        IQueryHandler<GetOrderQuery, OrderDto> handler,
        CancellationToken cancellationToken = default)
    {
        var result = await handler.HandleAsync(new GetOrderQuery(id), cancellationToken);
        return result.IsSuccess ? TypedResults.Ok(result.Value) : result.Error.ToProblem();
    }
}
```

### `tests/YourApp.Application.UnitTests/Orders/CreateOrderCommandHandlerTests.cs`

```csharp
using Moq;
using YourApp.Application.Abstractions;
using YourApp.Application.Orders.CreateOrder;
using YourApp.Domain.Orders;

namespace YourApp.Application.UnitTests.Orders;

public sealed class CreateOrderCommandHandlerTests
{
    private readonly Mock<IOrderRepository> _orders = new();
    private readonly Mock<IUnitOfWork> _unitOfWork = new();

    [Fact]
    public async Task HandleAsync_WhenCommandIsValid_SavesOrderAndReturnsId()
    {
        // Arrange
        var handler = new CreateOrderCommandHandler(_orders.Object, _unitOfWork.Object);

        // Act
        var result = await handler.HandleAsync(new("SKU-1", 2), TestContext.Current.CancellationToken);

        // Assert
        Assert.True(result.IsSuccess);
        _orders.Verify(
            x => x.AddAsync(It.Is<Order>(order => order.Id == result.Value), It.IsAny<CancellationToken>()),
            Times.Once);
        _unitOfWork.Verify(x => x.SaveChangesAsync(It.IsAny<CancellationToken>()), Times.Once);
    }

    [Fact]
    public async Task HandleAsync_WhenQuantityIsInvalid_ReturnsErrorWithoutSaving()
    {
        // Arrange
        var handler = new CreateOrderCommandHandler(_orders.Object, _unitOfWork.Object);

        // Act
        var result = await handler.HandleAsync(new("SKU-1", 0), TestContext.Current.CancellationToken);

        // Assert
        Assert.Equal(OrderErrors.InvalidQuantity, result.Error);
        _orders.Verify(x => x.AddAsync(It.IsAny<Order>(), It.IsAny<CancellationToken>()), Times.Never);
        _unitOfWork.Verify(x => x.SaveChangesAsync(It.IsAny<CancellationToken>()), Times.Never);
    }
}
```
